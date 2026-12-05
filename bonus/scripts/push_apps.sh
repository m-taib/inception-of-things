git clone http://gitea.gitlab.svc.cluster.local:3000/mtaib/iot-app.git iot-app

git clone http://gitlab.gitlab.local:8080/root/app.git local-app

cp ./iot-app/deployment.yaml ./local-app/
cp ./iot-app/ingress.yaml ./local-app/
cp ./iot-app/service.yaml ./local-app/

cd apps
git add .
git commit -m "add app files"
git push