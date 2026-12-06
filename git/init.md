#### Initial configurations
```
ssh-keygen -t rsa -b 4096 -C "replace-with-your-email@address.ngo"
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_rsa
git config --global user.name "Randolph"
git config --global user.email "replace-with-your-email@address.ngo"
```

#### Run ssh-agent during system start-up
```
systemctl --user enable ssh-agent
```
